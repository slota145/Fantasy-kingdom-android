class_name UnitPreview
extends Control
## Animated preview of a battle unit in a box: it walks across (hopping, or flying with its wing flaps),
## attacks, turns around and repeats. Uses the unit's SpriteFrames export (clips idle_se / attack_se).
## Every unit is drawn at the same scale (SCALE), so their sizes compare as in battle.

const SCALE := 2.0        # pixels per art pixel, the same for every unit
const GROUND := 22.0      # ground line this far above the bottom edge

var _stage: Node2D
var _sprite: AnimatedSprite2D
var _kind: String = ""
var _flyer: bool = false
var _t: float = 0.0
var _dir: float = 1.0
var _attacking: bool = false
var _pivot := Vector2(32, 52)
var _half_w: float = 16.0   # half the drawn width of the unit (on screen), so the walk stays inside the box


func _ready() -> void:
	clip_contents = true
	_stage = Node2D.new()
	add_child(_stage)
	_sprite = AnimatedSprite2D.new()
	_sprite.centered = false
	_stage.add_child(_sprite)
	_sprite.animation_finished.connect(_on_finished)


func set_unit(kind: String) -> void:
	_kind = kind
	var base := KilnFrames.unit_base(kind)
	_flyer = GameData.unit(kind).get("fly", false)
	var frames := load(base + ".tres") as SpriteFrames
	_sprite.sprite_frames = frames
	_pivot = KilnFrames.first_frame(base)[1]
	_sprite.offset = -_pivot
	# its drawn part (opaque pixels) above the ground point: the same scale for all, shrunk only if it would not fit
	var used := Rect2(0, 0, 32, 48)
	if frames.has_animation(&"idle_se"):
		var img := frames.get_frame_texture(&"idle_se", 0).get_image()
		if img != null:
			used = Rect2(img.get_used_rect())
	var h := maxf(size.y, custom_minimum_size.y)
	var w := maxf(size.x, custom_minimum_size.x)
	var tall := maxf(_pivot.y - used.position.y, 1.0)
	var s := minf(SCALE, minf((h - GROUND - 10.0) / tall, (w - 12.0) / maxf(used.size.x, 1.0)))
	_sprite.scale = Vector2(s, s)
	_half_w = used.size.x * 0.5 * s
	_t = 0.0
	_dir = 1.0
	_attacking = false
	_sprite.play(&"idle_se")
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.42, 0.64, 0.36))
	for i in 40:   # pixel-grass speckles
		var p := Vector2(fmod(i * 97.0, size.x), fmod(i * 53.0, size.y * 0.5) + size.y * 0.45)
		draw_rect(Rect2(p, Vector2(6, 6)), Color(0.36, 0.56, 0.3))


func _process(delta: float) -> void:
	if _kind == "":
		return
	var ground_y := size.y - GROUND
	if _attacking:
		_sprite.position.y = ground_y
		return
	_t += delta
	var span := clampf(size.x - _half_w * 2.0 - 16.0, 0.0, size.x * 0.5)   # big units walk less
	var x := size.x * 0.5 + _dir * (-span * 0.5 + span * clampf(_t / 2.2, 0.0, 1.0))
	var lift := 0.0
	if _flyer:
		lift = sin(_t * 2.6) * 3.0
	else:
		lift = absf(sin(_t * 11.0)) * 4.0 * _sprite.scale.y
	_sprite.position = Vector2(x, ground_y - lift)
	_sprite.flip_h = _dir < 0.0
	if _t >= 2.2:
		_attacking = true
		_sprite.play(&"attack_se")


func _on_finished() -> void:
	if _attacking:
		_attacking = false
		_t = 0.0
		_dir = -_dir
		_sprite.play(&"idle_se")
