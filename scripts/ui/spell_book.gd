class_name SpellBook
extends Control
## The hero's spellbook as an open book (PixelLab art, assets/ui/spellbook.png): spells with their PixelLab
## icons (assets/ui/spells/<spell>.png), PER_PAGE on each of the two pages; the arrows (or a swipe) turn the pages.
## Full-screen overlay: a dim backdrop, the book in the middle, an optional line and button under it.
## Used by the battle (spells onto the bar) and the hero card (learning). Emits `closed`.
##
## An entry: {spell, title, sub, desc, badge, badge_color, button (text or ""), button_disabled, on_press}.
## With no button the whole entry is the button (on_press on a tap); with neither, it is only shown.

signal closed

const BOOK := preload("res://assets/ui/spellbook.png")
const SCALE := 4.0
const PER_PAGE := 2
# the pages inside the book art (source pixels)
const PAGES: Array[Rect2] = [Rect2(19, 9, 79, 108), Rect2(129, 9, 86, 108)]   # the left one stops before the ribbon
const INK := Color(0.29, 0.18, 0.1)
const INK_SOFT := Color(0.36, 0.24, 0.14)

var _entries: Array = []
var _spread: int = 0
var _book: TextureRect
var _pages: Array[Control] = []
var _prev: Button
var _next: Button
var _folio: Label
var _footer: VBoxContainer
var _drag: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.08, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_book = TextureRect.new()
	_book.texture = BOOK
	_book.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_book.stretch_mode = TextureRect.STRETCH_SCALE
	_book.size = BOOK.get_size() * SCALE
	_book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_book)
	for r in PAGES:
		var page := VBoxContainer.new()
		page.position = r.position * SCALE
		page.size = r.size * SCALE
		page.add_theme_constant_override("separation", 6)
		_book.add_child(page)
		_pages.append(page)
	_prev = _arrow("◀", -1)
	_next = _arrow("▶", 1)
	_folio = Label.new()
	_folio.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_folio.add_theme_color_override("font_color", INK_SOFT)
	_folio.add_theme_font_size_override("font_size", 20)
	_folio.add_theme_constant_override("outline_size", 0)
	_folio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_folio.size = Vector2(120, 26)
	_folio.position = Vector2(_book.size.x * 0.5 - 60, (PAGES[0].end.y + 2) * SCALE - 26)
	_book.add_child(_folio)
	var close := Button.new()
	close.text = "✕"
	close.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	close.custom_minimum_size = Vector2(64, 64)
	UiTheme.style_button(close, true)
	close.position = Vector2(_book.size.x - 40, -24)
	close.pressed.connect(close_book)
	_book.add_child(close)
	_footer = VBoxContainer.new()
	_footer.alignment = BoxContainer.ALIGNMENT_CENTER
	_footer.add_theme_constant_override("separation", 6)
	add_child(_footer)
	resized.connect(_layout)
	_layout()


## Shows the book with these entries; keeps the open spread when `keep_page` (refresh after an action).
func open_book(entries: Array, keep_page: bool = false) -> void:
	_entries = entries
	if not keep_page:
		_spread = 0
	_spread = clampi(_spread, 0, _spreads() - 1)
	visible = true
	_fill()


func close_book() -> void:
	visible = false
	closed.emit()


## A line (hint) and buttons under the book, e.g. "back to the battle".
func set_footer(nodes: Array[Control]) -> void:
	for n in _footer.get_children():
		n.queue_free()
	for n in nodes:
		_footer.add_child(n)


func _layout() -> void:
	var s := size if size != Vector2.ZERO else get_viewport_rect().size
	var book_size := BOOK.get_size() * SCALE
	var footer_h := 90.0 if _footer.get_child_count() > 0 else 0.0
	_book.position = Vector2((s.x - book_size.x) * 0.5, maxf((s.y - book_size.y - footer_h) * 0.5, 4.0))
	_footer.position = Vector2(0, _book.position.y + book_size.y + 2)
	_footer.size = Vector2(s.x, footer_h)


func _spreads() -> int:
	return maxi(1, ceili(float(_entries.size()) / float(PER_PAGE * 2)))


func _turn(by: int) -> void:
	var to := clampi(_spread + by, 0, _spreads() - 1)
	if to != _spread:
		_spread = to
		_fill()


func _arrow(text: String, by: int) -> Button:
	var b := Button.new()
	b.text = text
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.custom_minimum_size = Vector2(64, 56)
	UiTheme.style_button(b, true)
	var page := PAGES[0] if by < 0 else PAGES[1]
	var x := (page.position.x - 4) * SCALE if by < 0 else page.end.x * SCALE - 60
	b.position = Vector2(x, (page.end.y + 2) * SCALE - 50)
	b.pressed.connect(_turn.bind(by))
	_book.add_child(b)
	return b


func _fill() -> void:
	_layout()
	for p in 2:
		for n in _pages[p].get_children():
			n.queue_free()
		for i in PER_PAGE:
			var at := (_spread * 2 + p) * PER_PAGE + i
			if at < _entries.size():
				_pages[p].add_child(_entry(_entries[at]))
	_prev.visible = _spread > 0
	_next.visible = _spread < _spreads() - 1
	_folio.text = "%d / %d" % [_spread + 1, _spreads()]


func _entry(e: Dictionary) -> Control:
	var has_button := String(e.get("button", "")) != ""
	var box: Control
	if has_button or not e.has("on_press"):
		box = Control.new()
	else:   # the whole entry is a flat button
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(e["on_press"])
		box = b
	box.custom_minimum_size = Vector2(0, PAGES[0].size.y * SCALE / PER_PAGE - 10)
	box.clip_contents = true
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	var icon := TextureRect.new()
	icon.texture = icon_of(String(e["spell"]))
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.custom_minimum_size = Vector2(64, 64)
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if bool(e.get("dim", false)):
		icon.modulate = Color(0.55, 0.5, 0.5)
	row.add_child(icon)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	col.add_child(_text(String(e.get("title", "")), 24, INK))
	if String(e.get("sub", "")) != "":
		col.add_child(_text(String(e["sub"]), 18, INK_SOFT))
	var desc := _text(String(e.get("desc", "")), 18, INK)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.max_lines_visible = 3
	col.add_child(desc)
	if String(e.get("badge", "")) != "":
		var badge := _text(String(e["badge"]), 17, e.get("badge_color", INK))
		badge.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(badge)
	if has_button:
		var b := Button.new()
		b.text = String(e["button"])
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.add_theme_font_size_override("font_size", 15)
		b.custom_minimum_size = Vector2(0, 40)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		UiTheme.style_button(b)
		b.disabled = bool(e.get("button_disabled", false))
		b.pressed.connect(e["on_press"])
		col.add_child(b)
	return box


func _text(t: String, font_size: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", c)
	l.add_theme_constant_override("outline_size", 0)   # ink on parchment: the theme's dark outline would blot it
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## A spell's PixelLab icon (null if it has none).
static func icon_of(spell: String) -> Texture2D:
	var path := "res://assets/ui/spells/%s.png" % spell
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _gui_input(event: InputEvent) -> void:   # a swipe across the book turns the page
	if event is InputEventScreenDrag:
		_drag += (event as InputEventScreenDrag).relative.x
	elif event is InputEventScreenTouch and not (event as InputEventScreenTouch).pressed:
		if absf(_drag) > 120.0:
			_turn(-1 if _drag > 0.0 else 1)
		_drag = 0.0
