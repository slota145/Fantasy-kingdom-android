class_name MenuBackdrop
extends Control
## Animated main menu backdrop (art: PixelLab, assets/ui/menu/): the landscape scaled to cover the screen,
## clouds drifting, a little dragon flying across now and then, the castle's flags waving.
## Looks only: never touches game state. Every layer is drawn in backdrop pixels (640x360), then scaled.

const DIR := "res://assets/ui/menu/"
const SIZE := Vector2(640, 360)            # the landscape's own pixels
const FLAGS_AT := Vector2(496, 20)         # where the flag frames sit on the landscape
const FLAG_FPS := 7.0
const DRAGON_FPS := 7.0                    # slow, heavy wingbeats
const DRAGON_SCALE := 0.5                  # far away: one dragon pixel = one screen pixel (half a landscape pixel)
const DRAGON_SPEED := 30.0                 # landscape px / s
const DRAGON_EVERY := Vector2(9.0, 16.0)   # seconds between flights (random in this range)
const CLOUD_FADE := Vector2(380.0, 470.0)  # clouds fade out between these x (they never pass in front of the castle)

var _bg: Texture2D
var _clouds: Array[Texture2D] = []
var _flags: Array[Texture2D] = []
var _dragon: Array[Texture2D] = []
var _cloud_state: Array[Vector3] = []   # x, y, speed (backdrop px / s)
var _time := 0.0
var _dragon_t := -1.0                   # seconds into the current flight, < 0 = waiting
var _dragon_wait := 4.0
var _dragon_y := 70.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_bg = load(DIR + "bg.png")
	for i in 3:
		_clouds.append(load(DIR + "cloud%d.png" % i))
		_cloud_state.append(Vector3(_rng.randf_range(-100, CLOUD_FADE.x), _rng.randf_range(8, 70), _rng.randf_range(2.0, 5.0)))
	_flags = _strip(load(DIR + "flags.png"), 144)
	_dragon = _strip(load(DIR + "dragon.png"), 64)


## The frames of a horizontal strip, `w` px each.
static func _strip(tex: Texture2D, w: int) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	if tex == null:
		return out
	for i in tex.get_width() / w:
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(i * w, 0, w, tex.get_height())
		out.append(at)
	return out


func _process(delta: float) -> void:
	_time += delta
	for i in _cloud_state.size():
		var c := _cloud_state[i]
		c.x += c.z * delta
		if c.x > CLOUD_FADE.y:   # faded out before the castle: comes back from the left
			c = Vector3(-140.0, _rng.randf_range(8, 70), _rng.randf_range(2.0, 5.0))
		_cloud_state[i] = c
	if _dragon_t < 0.0:
		_dragon_wait -= delta
		if _dragon_wait <= 0.0:
			_dragon_t = 0.0
			_dragon_y = _rng.randf_range(50, 110)   # over the mountains
	else:
		_dragon_t += delta
		if _dragon_x() > SIZE.x + 10.0:
			_dragon_t = -1.0
			_dragon_wait = _rng.randf_range(DRAGON_EVERY.x, DRAGON_EVERY.y)
	queue_redraw()


func _dragon_x() -> float:
	return -40.0 + _dragon_t * DRAGON_SPEED


func _draw() -> void:
	if _bg == null:
		return
	# cover: fill the screen whatever its shape, centred (a wide phone loses a little sky and meadow)
	var k := maxf(size.x / SIZE.x, size.y / SIZE.y)
	var off := (size - SIZE * k) * 0.5
	draw_set_transform(off.round(), 0.0, Vector2(k, k))
	draw_texture(_bg, Vector2.ZERO)
	for i in _clouds.size():
		var c := _cloud_state[i]
		var fade := 1.0 - clampf((c.x - CLOUD_FADE.x) / (CLOUD_FADE.y - CLOUD_FADE.x), 0.0, 1.0)
		fade *= clampf((c.x + 140.0) / 60.0, 0.0, 1.0)   # and fade in at the left edge
		draw_texture(_clouds[i], Vector2(c.x, c.y).round(), Color(1, 1, 1, 0.95 * fade))
	if not _flags.is_empty():
		draw_texture(_flags[int(_time * FLAG_FPS) % _flags.size()], FLAGS_AT)
	if _dragon_t >= 0.0 and not _dragon.is_empty():
		var y := _dragon_y + sin(_dragon_t * 0.9) * 8.0
		draw_set_transform(off.round() + (Vector2(_dragon_x(), y) * k).round(), 0.0, Vector2(k, k) * DRAGON_SCALE)
		draw_texture(_dragon[int(_dragon_t * DRAGON_FPS) % _dragon.size()], Vector2.ZERO)
	draw_set_transform(Vector2.ZERO)
