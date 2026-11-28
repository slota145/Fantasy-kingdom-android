class_name TouchCamera
extends Camera2D
## Camera for big 2D maps: one-finger drag pans, two-finger pinch zooms, a short tap emits `tapped`.
## Mouse works through touch emulation, plus wheel zoom for PC.

signal tapped(world_pos: Vector2)

@export var min_zoom: float = 0.3
@export var max_zoom: float = 2.5
var bounds := Rect2(-1e6, -1e6, 2e6, 2e6)

var _touches: Dictionary = {}
var _tap_start := Vector2.ZERO
var _tap_time: int = 0
var _tap_valid: bool = false
var _pinch: float = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position
			_tap_valid = _touches.size() == 1
			_tap_start = t.position
			_tap_time = Time.get_ticks_msec()
			_pinch = _distance()
		else:
			_touches.erase(t.index)
			if _tap_valid and _touches.is_empty() and t.position.distance_to(_tap_start) < 14.0 \
					and Time.get_ticks_msec() - _tap_time < 450:
				tapped.emit(get_canvas_transform().affine_inverse() * t.position)
			_tap_valid = false
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_touches[d.index] = d.position
		if _touches.size() == 1:
			if d.position.distance_to(_tap_start) >= 14.0:
				_tap_valid = false
			position -= d.relative / zoom
		elif _touches.size() >= 2:
			_tap_valid = false
			var dist := _distance()
			if _pinch > 0.0:
				zoom_by(dist / _pinch)
			_pinch = dist
		_clamp()
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(1.12)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(1.0 / 1.12)
	elif event is InputEventMagnifyGesture:
		zoom_by((event as InputEventMagnifyGesture).factor)
	elif event is InputEventPanGesture:
		position += (event as InputEventPanGesture).delta * 8.0 / zoom
		_clamp()


func _distance() -> float:
	var pts := _touches.values()
	return (pts[0] as Vector2).distance_to(pts[1]) if pts.size() >= 2 else 0.0


func zoom_by(factor: float) -> void:
	var z := clampf(zoom.x * factor, min_zoom, max_zoom)
	zoom = Vector2(z, z)
	_clamp()


func _clamp() -> void:
	position = position.clamp(bounds.position, bounds.end)
