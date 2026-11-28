class_name UnitPreview
extends Control
## Animated preview of a battle unit in a box: it walks across (hopping, or flying with its wing flaps),
## attacks, turns around and repeats. Uses the unit's SpriteFrames export (clips idle_se / attack_se).

var _stage: Node2D
var _sprite: AnimatedSprite2D
var _kind: String = ""
var _flyer: bool = false
var _t: float = 0.0
var _dir: float = 1.0
var _attacking: bool = false
var _pivot := Vector2(32, 52)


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
	var fs := float(frames.get_frame_texture(&"idle_se", 0).get_size().y) if frames.has_animation(&"idle_se") else 64.0
	var h := maxf(size.y, custom_minimum_size.y)
	var s := floorf(h * 0.8 / fs)
	s = clampf(s, 1.0, 4.0)
	_sprite.scale = Vector2(s, s)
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
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.25), false, 2.0)


func _process(delta: float) -> void:
	if _kind == "":
		return
	var ground_y := size.y * 0.84
	if _attacking:
		_sprite.position.y = ground_y
		return
	_t += delta
	var span := size.x * 0.5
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
