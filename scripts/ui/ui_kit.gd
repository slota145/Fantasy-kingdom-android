class_name UiKit
extends RefCounted
## Icon-first UI widgets shared by the map HUD, the province panel and the city screen: resource amounts as
## icon + number, unit tiles (picture + count), hero portraits and square action buttons (icon + short caption).
## Icons: assets/ui/icons/<key>.png (tools/make_ui_icons.py); unit pictures are cut from their SpriteKiln sprites.

const ICON_DIR := "res://assets/ui/icons/%s.png"
const TILE_BG := Color(0.18, 0.15, 0.28, 0.95)
const TILE_BORDER := Color(0.42, 0.36, 0.58)
const GOLD_BORDER := Color(0.92, 0.74, 0.3)
const BAD := Color(1.0, 0.55, 0.5)

static var _icons: Dictionary = {}    # key -> Texture2D (null when missing)
static var _thumbs: Dictionary = {}   # sprite base path -> Texture2D (the opaque area of the first frame)


static func icon(key: String) -> Texture2D:
	if not _icons.has(key):
		var path := ICON_DIR % key
		_icons[key] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _icons[key]


static func icon_rect(key: String, size: float) -> TextureRect:
	return tex_rect(icon(key), size)


static func tex_rect(tex: Texture2D, size: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(size, size)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func label(text: String, font: int, color: Color = Color(0.94, 0.94, 0.98)) -> Label:
	var l := Label.new()
	l.text = text
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.add_theme_font_size_override("font_size", font)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.18))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Icon + text side by side ("[coin] 900"); the tooltip names the resource.
static func amount(key: String, text: String, size: float = 26, font: int = 18, color: Color = Color.WHITE,
		tooltip: String = "") -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ir := icon_rect(key, size)
	ir.mouse_filter = Control.MOUSE_FILTER_PASS
	ir.tooltip_text = tooltip if tooltip != "" else TranslationServer.translate("RES_" + key.to_upper())
	box.add_child(ir)
	var l := label(text, font, color)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(l)
	return box


## A cost (or yield) as a flow of icon + number. have = the treasury: amounts it cannot pay turn red.
static func cost_row(cost: Dictionary, have: Dictionary = {}, size: float = 22, font: int = 17, plus: bool = false,
		decimals: bool = false) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 10)
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL   # in an HBox a flow would otherwise collapse to a column
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k: String in cost:
		var v := float(cost[k])
		if v == 0.0:
			continue
		var num := ("%.2f" % v).trim_suffix("0").trim_suffix("0").trim_suffix(".") if decimals else str(int(round(v)))
		var short := not have.is_empty() and float(have.get(k, 0.0)) < v
		flow.add_child(amount(k, ("+" if plus else "") + num, size, font, BAD if short else Color(1, 0.95, 0.82)))
	return flow


## The opaque part of a sprite's first frame (whole figure), for tiles and buttons.
static func thumb(base: String) -> Texture2D:
	if _thumbs.has(base):
		return _thumbs[base]
	var at: AtlasTexture = KilnFrames.first_frame(base)[0]
	var tex: Texture2D = at
	var img := at.atlas.get_image()
	if img != null:
		if img.is_compressed():
			img.decompress()
		var frame := img.get_region(Rect2i(at.region))
		var used := frame.get_used_rect()
		if used.size.x > 0:
			var side := maxi(used.size.x, used.size.y)
			var rect := Rect2i(used.position.x + used.size.x / 2 - side / 2, used.position.y + used.size.y - side, side, side)
			var sq := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
			sq.blit_rect(frame, rect.intersection(Rect2i(Vector2i.ZERO, frame.get_size())),
					rect.intersection(Rect2i(Vector2i.ZERO, frame.get_size())).position - rect.position)
			tex = ImageTexture.create_from_image(sq)
	_thumbs[base] = tex
	return tex


## A wooden tile (UiTheme): a gold border = highlighted (selected state), a coloured bg = that hue as a tint.
static func tile_style(border: Color = TILE_BORDER, bg: Color = TILE_BG) -> StyleBox:
	var hl := border == GOLD_BORDER
	var tint := Color.WHITE if bg.is_equal_approx(TILE_BG) else UiTheme.tint_for(bg)
	if bg.is_equal_approx(TILE_BG.lightened(0.12)):
		tint = Color(1.12, 1.08, 1.0)
	var s := UiTheme.tile("selected" if hl else "", Color(0.9, 0.84, 0.78) if hl else tint)
	s.set_content_margin_all(5)
	return s


## A unit tile: its picture in a square and the count under it (tooltip: the unit's name).
static func unit_tile(kind: String, count: int, size: float = 64, highlight: bool = false) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", tile_style(GOLD_BORDER if highlight else TILE_BORDER))
	p.tooltip_text = TranslationServer.translate(GameData.unit(kind).get("plural_key", kind))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(col)
	col.add_child(tex_rect(thumb(KilnFrames.unit_base(kind)), size))
	var l := label(str(count), int(size * 0.3))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(l)
	return p


## All units of an army as tiles, wrapping to the next row.
static func units_grid(units: Dictionary, size: float = 58) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	for k: String in units:
		if int(units[k]) > 0:
			flow.add_child(unit_tile(k, int(units[k]), size))
	return flow


## A square button: big icon (or picture) and a short caption under it.
static func action_button(key: String, caption: String, cb: Callable, size: Vector2 = Vector2(96, 96),
		tex: Texture2D = null) -> Button:
	var b := Button.new()
	b.custom_minimum_size = size
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.tooltip_text = caption
	b.set_meta("caption", caption)
	UiTheme.style_button(b, true)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 3
	col.offset_right = -3
	col.offset_top = 4
	col.offset_bottom = -3
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	var ir := tex_rect(tex if tex != null else icon(key), 0)
	ir.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(ir)
	var l := label(caption, 15 if caption.length() < 14 else 13)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.max_lines_visible = 2
	col.add_child(l)
	b.pressed.connect(cb)
	b.draw.connect(func() -> void: col.modulate = Color(1, 1, 1, 0.4) if b.disabled else Color.WHITE)
	return b


## An action with a price: the square button with the cost under the caption (red where the treasury is short).
static func cost_button(key: String, caption: String, cost: Dictionary, have: Dictionary, cb: Callable,
		size: Vector2 = Vector2(128, 112)) -> Button:
	var b := action_button(key, caption, cb, size)
	var col := b.get_child(0) as VBoxContainer
	var row := cost_row(cost, have, 16, 14)
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	col.add_child(row)
	return b


## A hero portrait tile with the level in the corner; tapping opens the hero.
static func hero_tile(h: Dictionary, cb: Callable, size: float = 72) -> Button:
	var b := action_button("", HeroArt.name_of(h), cb, Vector2(size + 16, size + 30), HeroArt.portrait(String(h["race"])))
	var lv := label(str(int(h["level"])), 16, Color(1, 0.92, 0.55))
	lv.position = Vector2(6, 2)
	b.add_child(lv)
	if not (h["offer"] as Array).is_empty():   # a level to choose: a gold border
		b.add_theme_stylebox_override("normal", tile_style(GOLD_BORDER))
	return b


## A wrapping row for action buttons and tiles.
static func flow(sep: int = 8) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", sep)
	f.add_theme_constant_override("v_separation", sep)
	return f


## A wide button: its text and, under it, the price as icons (red where the treasury is short).
static func text_cost_button(text: String, cost: Dictionary, have: Dictionary, cb: Callable,
		size: Vector2 = Vector2(260, 70), font: int = 18) -> Button:
	var b := Button.new()
	b.custom_minimum_size = size
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.set_meta("caption", text)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	var l := label(text, font)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(l)
	var row := cost_row(cost, have, 20, 16)
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	col.add_child(row)
	b.pressed.connect(cb)
	b.draw.connect(func() -> void: col.modulate = Color(1, 1, 1, 0.45) if b.disabled else Color.WHITE)
	return b


## Resource amounts in a row (the treasury).
static func treasury(res: Dictionary, size: float = 26, font: int = 18) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	for k in Campaign.RESOURCES:
		box.add_child(amount(k, str(int(res.get(k, 0.0))), size, font))
	return box
