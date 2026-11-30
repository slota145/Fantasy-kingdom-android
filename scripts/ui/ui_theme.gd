class_name UiTheme
extends RefCounted
## The game's look: warm wood with gold trim (PixelLab pieces in assets/ui/kit/, 1 texture px = 1 UI unit).
## build() makes the global Theme (Settings applies it to the root window, so every scene gets it); the static
## helpers give 9-slice style boxes for code that builds its UI by hand (tinted with modulate where a colour means
## something: built, allied, enemy...).

const KIT := "res://assets/ui/kit/%s.png"
const FONT := "res://assets/fonts/Jersey15FK-Regular.ttf"   # Jersey 15 scaled 1.3x (unitsPerEm 1350->1040; SIL OFL 1.1, assets/fonts/Jersey15-OFL.txt): pixel look + Polish letters
const TEXT := Color(1.0, 0.95, 0.84)
const TEXT_DIM := Color(0.78, 0.7, 0.62)
const OUTLINE := Color(0.14, 0.07, 0.12)
const GOLD := Color(0.99, 0.84, 0.42)

## Piece -> 9-slice insets (left, top, right, bottom) in texture px, measured on the PixelLab output.
const SLICE := {
	"panel": [44, 44, 44, 44], "frame": [22, 22, 22, 22], "button": [9, 9, 9, 9], "tile": [11, 11, 11, 11],
	"slot": [12, 12, 12, 12], "ribbon": [18, 6, 18, 6], "bar": [10, 6, 10, 6], "strip": [12, 8, 12, 10],
}
## Space between the frame's edge and the content (where it differs from the slice).
const CONTENT := {
	"panel": [30, 28, 30, 28], "frame": [12, 12, 12, 12], "button": [10, 6, 10, 7], "tile": [6, 6, 6, 6],
	"slot": [6, 6, 6, 6], "ribbon": [26, 4, 26, 6], "bar": [4, 4, 4, 4], "strip": [12, 6, 12, 8],
}

static var _tex: Dictionary = {}
static var _theme: Theme = null


static func tex(piece: String) -> Texture2D:
	if not _tex.has(piece):
		var path := KIT % piece
		_tex[piece] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _tex[piece]


## A 9-slice box of a kit piece; base = the piece whose slice/content margins apply (button_pressed -> button).
static func box(piece: String, tint: Color = Color.WHITE, base: String = "") -> StyleBoxTexture:
	var b := base if base != "" else piece.get_slice("_", 0)
	var s := StyleBoxTexture.new()
	s.texture = tex(piece)
	var m: Array = SLICE.get(b, [8, 8, 8, 8])
	s.texture_margin_left = m[0]
	s.texture_margin_top = m[1]
	s.texture_margin_right = m[2]
	s.texture_margin_bottom = m[3]
	var c: Array = CONTENT.get(b, m)
	s.content_margin_left = c[0]
	s.content_margin_top = c[1]
	s.content_margin_right = c[2]
	s.content_margin_bottom = c[3]
	s.modulate_color = tint
	return s


## Big window (popups, screens): wooden frame with gold corner brackets.
static func panel(tint: Color = Color.WHITE) -> StyleBoxTexture:
	return box("panel", tint)


## Slim gold-cornered frame: side panels, cards, HUD boxes.
static func frame(tint: Color = Color.WHITE) -> StyleBoxTexture:
	return box("frame", tint)


## Square wooden tile (unit tiles, square buttons); state: "", pressed, disabled, selected.
static func tile(state: String = "", tint: Color = Color.WHITE) -> StyleBoxTexture:
	return box("tile" if state == "" else "tile_" + state, tint, "tile")


## The wooden plank button in one state: "", pressed, disabled, selected.
static func button(state: String = "", tint: Color = Color.WHITE) -> StyleBoxTexture:
	return box("button" if state == "" else "button_" + state, tint, "button")


## Puts the kit look on one button: plank (wide buttons) or tile (square icon buttons). toggle: a button that
## stays on (spell armed, auto battle) shows the bright "selected" plank while on.
static func style_button(b: BaseButton, square: bool = false, tint: Color = Color.WHITE, toggle: bool = false) -> void:
	var base := "tile" if square else "button"
	var on := base + ("_selected" if toggle else "_pressed")
	b.add_theme_stylebox_override("normal", box(base, tint, base))
	b.add_theme_stylebox_override("hover", box(base, tint.lightened(0.12), base))
	b.add_theme_stylebox_override("pressed", box(on, tint, base))
	b.add_theme_stylebox_override("hover_pressed", box(on, tint, base))
	if toggle:
		b.add_theme_color_override("font_pressed_color", Color.WHITE)
		b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	b.add_theme_stylebox_override("disabled", box(base + "_disabled", tint, base))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


## The tint that carries an old flat background colour onto the wood: the game's neutral dark violet -> none,
## anything with a clear hue (green = built, red = enemy...) -> that hue, softened.
static func tint_for(c: Color) -> Color:
	if c.s < 0.5 and (c.h > 0.6 and c.h < 0.85 or c.s < 0.15):
		return Color(1, 1, 1, c.a)
	return Color.from_hsv(c.h, 0.5, 1.0, c.a)


## A slim frame standing in for an old flat panel of that colour; margin < 0 keeps the frame's own.
static func frame_for(c: Color, margin: float = -1.0) -> StyleBoxTexture:
	var s := frame(tint_for(c))
	if margin >= 0.0:
		s.set_content_margin_all(maxf(margin, 8.0))
	return s


## A bar's fill: red (health, progress), blue (mana) or white (tinted to any colour with tint).
static func bar_fill(color: String = "red", tint: Color = Color.WHITE) -> StyleBoxTexture:
	var s := box("bar_" + color, tint, "bar")
	s.set_content_margin_all(0)
	return s


static func build() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	if ResourceLoader.exists(FONT):
		t.default_font = load(FONT) as Font
	# Text: warm light with a dark outline, readable on wood and on the map.
	for type in ["Label", "Button", "CheckBox", "CheckButton", "OptionButton", "LinkButton", "MenuButton"]:
		t.set_color("font_color", type, TEXT)
		t.set_color("font_outline_color", type, OUTLINE)
		t.set_constant("outline_size", type, 4)
	for type in ["Button", "OptionButton", "MenuButton"]:
		t.set_color("font_hover_color", type, Color.WHITE)
		t.set_color("font_pressed_color", type, GOLD)
		t.set_color("font_hover_pressed_color", type, GOLD)
		t.set_color("font_focus_color", type, TEXT)
		t.set_color("font_disabled_color", type, TEXT_DIM)
		t.set_stylebox("normal", type, button())
		t.set_stylebox("hover", type, button("", Color(1.12, 1.08, 1.0)))
		t.set_stylebox("pressed", type, button("pressed"))
		t.set_stylebox("hover_pressed", type, button("pressed"))
		t.set_stylebox("disabled", type, button("disabled"))
		t.set_stylebox("focus", type, StyleBoxEmpty.new())
	t.set_color("icon_normal_color", "Button", Color.WHITE)
	t.set_color("icon_disabled_color", "Button", Color(1, 1, 1, 0.45))
	# Panels.
	t.set_stylebox("panel", "PanelContainer", frame())
	t.set_stylebox("panel", "Panel", frame())
	t.set_stylebox("panel", "PopupPanel", panel())
	t.set_stylebox("panel", "PopupMenu", frame())
	t.set_stylebox("panel", "AcceptDialog", panel())
	t.set_stylebox("panel", "TooltipPanel", frame())
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_color("font_outline_color", "TooltipLabel", OUTLINE)
	t.set_constant("outline_size", "TooltipLabel", 4)
	# Bars and sliders.
	t.set_stylebox("background", "ProgressBar", box("bar"))
	t.set_stylebox("fill", "ProgressBar", bar_fill("red"))
	t.set_color("font_color", "ProgressBar", TEXT)
	t.set_color("font_outline_color", "ProgressBar", OUTLINE)
	t.set_constant("outline_size", "ProgressBar", 4)
	var track := box("bar")
	track.content_margin_top = 8
	track.content_margin_bottom = 8
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", bar_fill("red"))
	t.set_stylebox("grabber_area_highlight", "HSlider", bar_fill("red", Color(1.1, 1.1, 1.1)))
	t.set_icon("grabber", "HSlider", tex("knob"))
	t.set_icon("grabber_highlight", "HSlider", tex("knob"))
	t.set_icon("grabber_disabled", "HSlider", tex("knob"))
	# Tabs.
	for type in ["TabContainer", "TabBar"]:
		t.set_stylebox("tab_unselected", type, button())
		t.set_stylebox("tab_hovered", type, button())
		t.set_stylebox("tab_selected", type, button("selected"))
		t.set_stylebox("tab_disabled", type, button("disabled"))
		t.set_stylebox("tab_focus", type, StyleBoxEmpty.new())
		t.set_color("font_selected_color", type, OUTLINE)
		t.set_color("font_unselected_color", type, TEXT)
		t.set_color("font_hovered_color", type, Color.WHITE)
		t.set_color("font_outline_color", type, OUTLINE)
	t.set_stylebox("panel", "TabContainer", frame())
	# Text fields.
	t.set_stylebox("normal", "LineEdit", box("slot"))
	t.set_stylebox("focus", "LineEdit", StyleBoxEmpty.new())
	t.set_color("font_color", "LineEdit", TEXT)
	# Scroll bars: thin gold-on-wood.
	for type in ["VScrollBar", "HScrollBar"]:
		var g := StyleBoxFlat.new()
		g.bg_color = Color(0.81, 0.54, 0.11)
		g.set_corner_radius_all(4)
		g.set_content_margin_all(4)
		var sc := StyleBoxFlat.new()
		sc.bg_color = Color(0.16, 0.08, 0.12, 0.6)
		sc.set_corner_radius_all(4)
		sc.set_content_margin_all(4)
		t.set_stylebox("scroll", type, sc)
		t.set_stylebox("grabber", type, g)
		t.set_stylebox("grabber_highlight", type, g)
		t.set_stylebox("grabber_pressed", type, g)
	_theme = t
	return t


## The menu landscape (animated, MenuBackdrop) dimmed behind a screen: added as parent's first children.
static func add_backdrop(parent: Control, dim: float = 0.62) -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.1, 0.06, 0.14, dim)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(shade)
	parent.move_child(shade, 0)
	var back := MenuBackdrop.new()
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(back)
	parent.move_child(back, 0)
